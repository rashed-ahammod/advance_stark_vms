package com.example.stark_group_vms.controller;

import com.example.stark_group_vms.dto.MetaResponse;
import com.example.stark_group_vms.service.MetaService;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/meta")
public class MetaController {

    private final MetaService metaService;

    public MetaController(MetaService metaService) {
        this.metaService = metaService;
    }

    @GetMapping
    public ResponseEntity<MetaResponse> getMeta() {
        return ResponseEntity.ok(metaService.getMeta());
    }
}
